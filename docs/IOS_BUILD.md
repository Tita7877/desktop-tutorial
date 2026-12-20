# Сборка TitaVpnCL для iPhone и iPad

Apple не позволяет собрать и подписать Network Extension на Windows. Для iOS нужен
**macOS 14+**, **Xcode 16+**, **Flutter 3.50+** и **платный Apple Developer Account**
(бесплатный аккаунт не даёт entitlement `Network Extensions`).

Все Swift-исходники уже лежат в репозитории. Останется добавить Packet Tunnel target в
Xcode и подключить Swift-пакет **MXray** — он содержит Xray-core 26.11.9 с VLESS,
VMess, Trojan, Shadowsocks и TUN-мостом для NetworkExtension.

## 0. Идентификаторы, которые используются в коде

| Что | Значение |
|---|---|
| Bundle ID приложения | `com.titavpncl.titavpncl` |
| Bundle ID расширения | `com.titavpncl.titavpncl.PacketTunnel` |
| App Group | `group.com.titavpncl.titavpncl` |
| Имя target расширения | `PacketTunnel` |
| Swift-модуль расширения | `PacketTunnel` |

Если вы меняете Bundle ID, синхронно поменяйте:

- `ios/Runner/TitaVpnPlugin.swift` — `appGroupId`, `providerBundleId`;
- `ios/PacketTunnel/PacketTunnelProvider.swift` — `appGroup`;
- оба файла `.entitlements`;
- Bundle Identifier target-ов в Xcode.

## 1. Подготовка

```bash
flutter pub get
open ios/Runner.xcworkspace
```

Откройте **именно `.xcworkspace`**, а не `.xcodeproj`.

В Xcode выберите target **Runner** → **Signing & Capabilities**:

1. Укажите свою **Team**.
2. Bundle Identifier: `com.titavpncl.titavpncl` (или свой, с теми же правками в коде).
3. Нажмите **+ Capability** → **App Groups** → добавьте
   `group.com.titavpncl.titavpncl`.
4. Нажмите **+ Capability** → **Network Extensions** → отметьте **Packet Tunnel**.
5. В **Build Settings** → **Code Signing Entitlements** укажите
   `Runner/Runner.entitlements` (файл уже есть в проекте).

В [developer.apple.com](https://developer.apple.com/account/) у вашего App ID должны быть
включены **App Groups** и **Network Extensions**. После изменения возможностей обновите
provisioning profiles (Xcode → Settings → Accounts → Download Manual Profiles).

## 2. Добавьте Packet Tunnel extension

1. **File → New → Target… → Network Extension**.
2. Product Name: **PacketTunnel**.
3. Provider Type: **Packet Tunnel**.
4. Language: **Swift**. Снимите галочки с тестов/часового пояса, если предлагаются.
5. В диалоге активации схемы выберите **Activate** (или потом добавьте target в схему
   Runner).
6. У target **PacketTunnel** → **General**:
   - Bundle Identifier: `com.titavpncl.titavpncl.PacketTunnel`;
   - Deployment Target: **iOS 15.0**;
   - Team: та же, что у Runner.
7. **Signing & Capabilities** для PacketTunnel:
   - **App Groups** → `group.com.titavpncl.titavpncl`;
   - **Network Extensions** → **Packet Tunnel**;
   - **Code Signing Entitlements** → `PacketTunnel/PacketTunnel.entitlements`.
8. Замените автоматически созданные файлы нашими:
   - `PacketTunnel/PacketTunnelProvider.swift` — содержимое из
     `ios/PacketTunnel/PacketTunnelProvider.swift`;
   - `PacketTunnel/Info.plist` — из `ios/PacketTunnel/Info.plist`;
   - `PacketTunnel/PacketTunnel.entitlements` — из
     `ios/PacketTunnel/PacketTunnel.entitlements`.
   Файлы должны входить в target **PacketTunnel** (File Inspector → Target Membership).
9. В **Build Settings** → **Info.plist File** укажите
   `PacketTunnel/Info.plist`.
10. Убедитесь, что в `Info.plist` есть:
    ```xml
    <key>NSExtension</key>
    <dict>
      <key>NSExtensionPointIdentifier</key>
      <string>com.apple.networkextension.packet-tunnel</string>
      <key>NSExtensionPrincipalClass</key>
      <string>$(PRODUCT_MODULE_NAME).PacketTunnelProvider</string>
    </dict>
    ```

## 3. Подключите MXray (Xray-core)

1. **File → Add Package Dependencies…**
2. URL: `https://github.com/themoein100/MXray.git`
3. Dependency Rule: **Up to Next Major Version**, начиная с **1.1.8**.
4. В окне выбора продуктов оставьте **MXray** и выберите target **PacketTunnel**.
   **Не добавляйте MXray в Runner** — в одном процессе должен быть только один Go-runtime,
   иначе расширение упадёт при старте.
5. Соберите target PacketTunnel (⌘B). SwiftPM скачает `LibXray.xcframework` (~500 МБ).

Пакет даёт `XrayBridge`, `SniffingConfiguration`, `XrayTuningPreset`, `XrayConfiguration`.
Провайдер уже использует их.

## 4. Проверьте Runner-плагин

`ios/Runner/TitaVpnPlugin.swift` уже добавлен в Runner target в `project.pbxproj`.
Проверьте: выделите файл → File Inspector → **Target Membership: Runner** должен быть
включён.

`AppDelegate.swift` регистрирует плагин:

```swift
func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
  GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "TitaVpnPlugin") {
    TitaVpnPlugin.register(with: registrar)
  }
}
```

## 5. Запуск на устройстве

1. Подключите iPhone по кабелю, включите **Developer Mode**.
2. В Xcode выберите схему **Runner** и своё устройство.
3. **Run** (⌘R).
4. При первом подключении iOS покажет запрос «TitaVpnCL хочет добавить конфигурацию VPN» —
   разрешите.
5. Импортируйте VLESS/VMess/Trojan/SS-ссылку и нажмите на пингвина.
6. В статус-баре появится значок VPN. Если пингвин танцует, туннель поднят.

Симулятор iOS **не** запускает Packet Tunnel; проверяйте только на реальном устройстве.

## 6. Archive / TestFlight

1. Target Runner → **Any iOS Device (arm64)**.
2. **Product → Archive**.
3. Organizer → **Distribute App** → App Store Connect / TestFlight.
4. Для внешнего тестирования Apple проверит приложение; VPN-приложения должны соблюдать
   App Store Review Guidelines (никаких скрытых функций, понятное описание, политика
   конфиденциальности).

## 7. Диагностика

| Симптом | Что проверить |
|---|---|
| `Failed to load provisioning profile` | App Group/Network Extension не включены в App ID; обновите профили |
| VPN-конфиг не появляется | у Runner не включён Network Extensions entitlement / плагин не зарегистрирован |
| Расширение падает сразу | MXray подключён и к Runner, и к PacketTunnel (два Go runtime), либо неверный `NSExtensionPrincipalClass` |
| `Xray не запустился` | лог в приложении → «Логи ядра»; проверьте конфиг и доступность сервера |
| Туннель есть, интернета нет | сервер/протокол; попробуйте выключить анти-DPI, сменить транспорт, отключить Mux |
| Расширение убивает iOS | превышен лимит памяти (~50 МБ); не добавляйте огромные geo-файлы, используйте `.mobile` preset (уже включён) |
| Ошибка Reality + WebSocket | Xray не поддерживает; используйте Reality TCP/gRPC/XHTTP или TLS+WS |

Консоль расширения:

```bash
log stream --predicate 'process == "PacketTunnel"' --level debug
```

## 8. Если меняете идентификаторы

1. Runner Bundle ID: `PRODUCT_BUNDLE_IDENTIFIER` в Xcode.
2. PacketTunnel Bundle ID: обязательно с префиксом Runner ID.
3. App Group: `group.<ваш bundle id>`.
4. `TitaVpnPlugin.swift`: `appGroupId`, `providerBundleId`.
5. `PacketTunnelProvider.swift`: `appGroup`.
6. Оба `.entitlements` и обе capability в Xcode.
7. Пересоздайте provisioning profiles.

## 9. sing-box на iOS (опционально)

В приложении есть переключатель ядра **Xray / sing-box**, но iOS-часть
`ios/PacketTunnel` реализует только Xray (MXray). Чтобы включить sing-box на iPhone:

1. На macOS выполните в корне проекта:

   ```bash
   dart run sing_box:setup_ios
   ```

   Плагин добавит свой Network Extension target и entitlements. Не добавляйте
   `libbox` в Runner — в одном процессе должен быть только один Go-runtime.
2. В Xcode подпишите новый extension тем же App Group и provisioning profile.
3. Пересоберите `Runner`.

Важно: на iOS два расширения одновременно работать не могут. Пока в проекте
настроено только Xray-расширение; для sing-box нужно заменить/добавить расширение
по шагам выше и собрать отдельную сборку. На Android оба ядра уже в одном APK.

## Что уже реализовано в iOS-коде

- `TitaVpnPlugin.swift`: `NETunnelProviderManager`, установка/запуск/остановка VPN,
  статус, статистика, логи через App Group.
- `PacketTunnelProvider.swift`: `NEPacketTunnelNetworkSettings` (IPv4/IPv6, DNS, MTU 1400,
  исключение локальных сетей), старт MXray `XrayBridge`, счётчики трафика, обработка
  ошибок, запись логов.
- Конфиг Xray генерируется тем же Dart-кодом, что и на Android; различия только в TUN
  и способе передачи fd.
- sing-box на iOS подключается через официальный setup-скрипт плагина (см. раздел 9);
  в текущем `PacketTunnel` он не встроен.

Готового `.ipa` в репозитории нет: для установки на iPhone его нужно подписать вашим
сертификатом. Это ограничение Apple, а не проекта.
