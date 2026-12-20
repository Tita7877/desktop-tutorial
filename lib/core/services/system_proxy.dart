import 'dart:ffi';
import 'dart:io';

/// Turns the Windows system proxy on/off for the local engine.
///
/// macOS/Linux are intentionally `supported == false`: there is no universal
/// system-wide proxy switch, so the app exposes 127.0.0.1:<port> and the user
/// can point the browser/system settings at it.
class SystemProxy {
  static bool get supported => Platform.isWindows;

  static const _key =
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings';

  static File get _marker {
    final appData = Platform.environment['APPDATA'];
    if (Platform.isWindows && appData != null && appData.isNotEmpty) {
      return File('$appData\\TitaVpnCL\\proxy.marker');
    }
    return File('${Directory.systemTemp.path}/titavpncl.proxy.marker');
  }

  /// Restores the system proxy after an abnormal termination.
  ///
  /// Only touches the registry when the marker written by [setEnabled] is
  /// present, so a proxy configured by the user or another app is untouched.
  static Future<void> cleanupStale() async {
    try {
      if (await _marker.exists()) await setEnabled(false);
    } catch (_) {}
  }

  static Future<bool> setEnabled(bool enabled, [String? server]) async {
    if (!Platform.isWindows) return false;
    try {
      if (enabled) {
        if (server == null || server.isEmpty) return false;
        await Process.run('reg', [
          'add',
          _key,
          '/v',
          'ProxyServer',
          '/t',
          'REG_SZ',
          '/d',
          server,
          '/f',
        ]);
        await Process.run('reg', [
          'add',
          _key,
          '/v',
          'ProxyOverride',
          '/t',
          'REG_SZ',
          '/d',
          '<local>',
          '/f',
        ]);
      }
      await Process.run('reg', [
        'add',
        _key,
        '/v',
        'ProxyEnable',
        '/t',
        'REG_DWORD',
        '/d',
        enabled ? '1' : '0',
        '/f',
      ]);
      if (enabled) {
        await _marker.parent.create(recursive: true);
        await _marker.writeAsString(server ?? '');
      } else {
        if (await _marker.exists()) await _marker.delete();
      }
      _refresh();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Notifies WinINet that Internet Settings changed, so running apps pick
  /// the new proxy up without a restart.
  static void _refresh() {
    try {
      final wininet = DynamicLibrary.open('wininet.dll');
      final setOption = wininet
          .lookupFunction<
            Int32 Function(IntPtr, Uint32, Pointer<Void>, Uint32),
            int Function(int, int, Pointer<Void>, int)
          >('InternetSetOptionW');
      const internetOptionSettingsChanged = 39;
      const internetOptionRefresh = 37;
      setOption(0, internetOptionSettingsChanged, nullptr, 0);
      setOption(0, internetOptionRefresh, nullptr, 0);
    } catch (_) {
      // The registry change still applies to new connections.
    }
  }
}
