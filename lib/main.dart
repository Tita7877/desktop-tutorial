import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'core/services/app_controller.dart';
import 'core/services/storage_service.dart';
import 'core/services/vpn_bridge.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  final storage = await StorageService.create();
  final controller = AppController(storage: storage, bridge: VpnBridge());
  await controller.init();

  runApp(TitaVpnApp(controller: controller));
}
