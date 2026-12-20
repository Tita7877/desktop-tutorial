import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/services/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/app_scope.dart';
import '../widgets/aurora_background.dart';
import '../widgets/glass_card.dart';
import 'import_screen.dart';

/// Opens the "add proxy" menu from the + button on the home screen.
Future<void> showAddProxySheet(
  BuildContext context, {
  required VoidCallback onImported,
}) async {
  final controller = AppScope.of(context);
  var isTv = false;
  try {
    isTv =
        await const MethodChannel('titavpncl/vpn').invokeMethod<bool>('isTv') ??
        false;
  } catch (_) {
    // Not Android (or an old build): no TV flag.
  }
  final canScanQr =
      !kIsWeb &&
      (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) &&
      !isTv;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      return Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(top: BorderSide(color: Color(0x22FFFFFF))),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Добавить подключение',
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                const Text(
                  'Ссылка, подписка или QR-код от вашей панели',
                  style: TextStyle(color: AppColors.faint, fontSize: 11.5),
                ),
                const SizedBox(height: 16),
                if (canScanQr)
                  _AddTile(
                    icon: Icons.qr_code_scanner_rounded,
                    title: 'Сканировать QR',
                    subtitle: 'Наведите камеру на QR-код конфига или подписки',
                    onTap: () async {
                      Navigator.of(sheetContext).pop();
                      final value = await Navigator.of(context).push<String>(
                        MaterialPageRoute(
                          builder: (_) => const QrScannerScreen(),
                        ),
                      );
                      if (value == null || value.trim().isEmpty) return;
                      if (!context.mounted) return;
                      await _importPayload(
                        context,
                        controller,
                        value,
                        onImported: onImported,
                      );
                    },
                  ),
                const SizedBox(height: 9),
                _AddTile(
                  icon: Icons.content_paste_rounded,
                  title: 'Вставить из буфера',
                  subtitle: 'Ссылка, JSON или URL подписки',
                  onTap: () async {
                    final data = await Clipboard.getData(Clipboard.kTextPlain);
                    final text = data?.text?.trim() ?? '';
                    if (!context.mounted) return;
                    if (text.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Буфер обмена пуст')),
                      );
                      return;
                    }
                    Navigator.of(sheetContext).pop();
                    await _importPayload(
                      context,
                      controller,
                      text,
                      onImported: onImported,
                    );
                  },
                ),
                const SizedBox(height: 9),
                _AddTile(
                  icon: Icons.edit_note_rounded,
                  title: 'Ввести вручную',
                  subtitle: 'Ссылки или URL подписки с клавиатуры',
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    final imported = await Navigator.of(context).push<bool>(
                      MaterialPageRoute(
                        builder: (_) => const ManualImportScreen(),
                      ),
                    );
                    if (imported == true) onImported();
                  },
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _AddTile extends StatelessWidget {
  const _AddTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: AppColors.cyan.withValues(alpha: 0.10),
              border: Border.all(color: AppColors.cyan.withValues(alpha: 0.20)),
            ),
            child: Icon(icon, color: AppColors.cyanSoft, size: 20),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: AppColors.faint,
                    fontSize: 10.5,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.faint,
            size: 20,
          ),
        ],
      ),
    );
  }
}

Future<void> _importPayload(
  BuildContext context,
  AppController controller,
  String payload, {
  required VoidCallback onImported,
}) async {
  final text = payload.trim();
  if (text.isEmpty) return;

  final looksLikeSubscription =
      (text.startsWith('http://') || text.startsWith('https://')) &&
      !text.contains('\n');
  try {
    if (looksLikeSubscription) {
      final result = await controller.importSubscription(text);
      if (!context.mounted) return;
      if (result.profiles.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Подписка добавлена: ${result.profiles.length}'),
          ),
        );
        onImported();
      } else {
        final error = result.errors.isEmpty
            ? 'В подписке не найдено новых профилей'
            : result.errors.first;
        await _showImportError(context, error);
      }
    } else {
      final result = await controller.importLinks(text);
      if (!context.mounted) return;
      if (result.profiles.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Добавлено профилей: ${result.profiles.length}'),
          ),
        );
        onImported();
      } else {
        final error = result.errors.isEmpty
            ? 'Не удалось разобрать данные'
            : result.errors.first;
        await _showImportError(context, error);
      }
    }
  } catch (e) {
    if (!context.mounted) return;
    await _showImportError(context, '$e');
  }
}

Future<void> _showImportError(BuildContext context, String message) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Не удалось добавить'),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Понятно'),
        ),
      ],
    ),
  );
}

class ManualImportScreen extends StatelessWidget {
  const ManualImportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: AuroraBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 18, 2),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Добавить вручную',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text(
                            'Ссылки или подписка',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ImportScreen(
                  showHeader: false,
                  onImported: () => Navigator.of(context).pop(true),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class QrScannerScreen extends StatefulWidget {
  const QrScannerScreen({super.key});

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> {
  late final MobileScannerController _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _handled = false;

  @override
  void initState() {
    super.initState();
    _controller.start();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    final value = capture.barcodes
        .map((barcode) => barcode.rawValue)
        .whereType<String>()
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .firstOrNull;
    if (value == null) return;
    _handled = true;
    _controller.stop();
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(controller: _controller, onDetect: _onDetect),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.55),
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.75),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: () => _controller.toggleTorch(),
                        icon: const Icon(
                          Icons.flashlight_on_rounded,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Container(
                  width: 250,
                  height: 250,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: AppColors.cyan, width: 2.5),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.cyan.withValues(alpha: 0.20),
                        blurRadius: 30,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 26),
                const Text(
                  'Наведите камеру на QR-код',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Конфиг, JSON или ссылка на подписку',
                  style: TextStyle(color: AppColors.muted, fontSize: 11.5),
                ),
                const Spacer(flex: 2),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
