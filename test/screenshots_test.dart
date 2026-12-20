// Renders the main screens to store/play/screenshots without a device.
//
// Run with:
//   flutter test test/screenshots_test.dart
//
// The test writes 1080x1920 PNG files (360x640 logical at 3x) and is skipped
// in normal `flutter test` runs unless TITAVPN_SCREENSHOTS=1 is set.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:titavpncl/app.dart';
import 'package:titavpncl/core/models/app_settings.dart';
import 'package:titavpncl/core/models/connection_state.dart';
import 'package:titavpncl/core/models/proxy_profile.dart';
import 'package:titavpncl/core/parsers/link_parser.dart';
import 'package:titavpncl/core/services/app_controller.dart';
import 'package:titavpncl/core/services/storage_service.dart';
import 'package:titavpncl/core/services/vpn_bridge.dart';

class _SilentBridge extends VpnBridge {
  @override
  Future<Map<String, dynamic>> init({bool loadXray = true}) async =>
      <String, dynamic>{};

  @override
  bool get available => false;

  @override
  Future<CoreStatus> status() async => CoreStatus.disconnected;

  @override
  Future<List<CoreLog>> logs({int afterId = 0}) async => const [];
}

const _links = [
  'vless://11111111-1111-1111-1111-111111111111@ams.example.com:443'
      '?type=ws&security=tls&sni=ams.example.com&path=%2Fws#Amsterdam',
  'vless://22222222-2222-2222-2222-222222222222@fra.example.com:443'
      '?type=grpc&security=tls&sni=fra.example.com&serviceName=grpc#Frankfurt',
  'vless://33333333-3333-3333-3333-333333333333@sto.example.com:443'
      '?type=tcp&security=reality&sni=sto.example.com&pbk=abcdefghijklmnopqrstuvwxyz0123456789ABCDEFG&fp=chrome&sid=ab12#Stockholm',
  'vless://44444444-4444-4444-4444-444444444444@sin.example.com:443'
      '?type=ws&security=tls&sni=sin.example.com&path=%2Fsg#Singapore',
  'vless://55555555-5555-5555-5555-555555555555@tyo.example.com:443'
      '?type=ws&security=tls&sni=tyo.example.com&path=%2Fjp#Tokyo',
];

Future<void> _loadFonts() async {
  final rubik = FontLoader('Rubik')
    ..addFont(rootBundle.load('assets/fonts/Rubik.ttf'));
  await rubik.load();

  // flutter_test replaces the icon font with the test font, so load the real
  // MaterialIcons font from the SDK cache for readable screenshots.
  final root = Platform.environment['FLUTTER_ROOT'];
  final candidates = <String>[
    if (root != null)
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    r'E:\tools\flutter\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf',
  ];
  for (final path in candidates) {
    final file = File(path);
    if (!file.existsSync()) continue;
    final bytes = await file.readAsBytes();
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
    await loader.load();
    break;
  }
}

Future<AppController> _seedController() async {
  SharedPreferences.setMockInitialValues({});
  final storage = await StorageService.create();
  final parsed = _links.map(LinkParser.parseOne).toList();
  final profiles = <ProxyProfile>[
    parsed[0].copyWith(subscriptionUrl: 'https://panel.example.com/sub/eu'),
    parsed[1].copyWith(subscriptionUrl: 'https://panel.example.com/sub/eu'),
    parsed[2].copyWith(subscriptionUrl: 'https://panel.example.com/sub/eu'),
    parsed[3].copyWith(subscriptionUrl: 'https://panel.example.com/sub/asia'),
    parsed[4].copyWith(subscriptionUrl: 'https://panel.example.com/sub/asia'),
  ];
  await storage.saveProfiles(profiles);
  await storage.saveActiveId(parsed[0].id);
  await storage.saveSubscriptions([
    const SubscriptionInfo(
      url: 'https://panel.example.com/sub/eu',
      title: 'Europe Premium',
      total: 322122547200,
      download: 73400320000,
      upload: 10737418240,
      expireAt: null,
    ),
    const SubscriptionInfo(
      url: 'https://panel.example.com/sub/asia',
      title: 'Asia Fast',
    ),
  ]);
  await storage.saveSettings(
    const AppSettings(collapsedGroups: ['https://panel.example.com/sub/asia']),
  );
  final controller = AppController(
    storage: storage,
    bridge: _SilentBridge(),
    autoPing: false,
    useDesktopEngine: false,
  );
  await controller.init();
  return controller;
}

Future<void> _capture(WidgetTester tester, GlobalKey key, String name) async {
  await tester.pump(const Duration(milliseconds: 600));
  // Decode Image.asset widgets (app logo) before rasterizing.
  await tester.runAsync(() async {
    for (final element in find.byType(Image).evaluate()) {
      final widget = element.widget as Image;
      await precacheImage(widget.image, element);
    }
  });
  await tester.pump(const Duration(milliseconds: 100));
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  ByteData? bytes;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 3);
    bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
  });
  final file = File('store/play/screenshots/$name');
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('render store screenshots', (tester) async {
    if (Platform.environment['TITAVPN_SCREENSHOTS'] != '1') {
      return;
    }
    await tester.runAsync(_loadFonts);
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = await _seedController();

    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: TitaVpnApp(controller: controller),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await _capture(tester, key, 'phone-01-home.png');

    await tester.tap(find.byIcon(Icons.add_rounded).first);
    await tester.pump(const Duration(milliseconds: 500));
    await _capture(tester, key, 'phone-02-add.png');
    await tester.tapAt(const Offset(12, 12));
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.text('Конфиги').last);
    await tester.pump(const Duration(milliseconds: 400));
    await _capture(tester, key, 'phone-03-profiles.png');

    await tester.tap(find.text('Настройки').last);
    await tester.pump(const Duration(milliseconds: 400));
    await _capture(tester, key, 'phone-05-settings.png');

    await tester.tap(find.text('Главная').last);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Amsterdam'));
    await tester.pump(const Duration(milliseconds: 500));
    await _capture(tester, key, 'phone-04-subscriptions.png');
  });
}
