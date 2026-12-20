# Архитектура TitaVpnCL

## Общий поток

```
Пользователь вставляет ссылку
        │
        ▼
LinkParser (Dart) ──► ProxyProfile
        │
        ▼
XrayConfigBuilder (Dart) ──► JSON-конфиг Xray
        │
        ▼
MethodChannel "titavpncl/vpn"
        │
        ├── Android: VpnService.establish() → tun.fd → CoreController.startLoop(json, fd)
        │                                Xray-core TUN inbound
        │
        └── iOS: NETunnelProviderManager → PacketTunnelProvider
                                 setTunnelNetworkSettings()
                                 MXray XrayBridge.start(json)
                                 socketpair + TUN inbound
```

Один и тот же JSON генерируется для обеих платформ. Платформенная часть отвечает только
за создание TUN и передачу файлового дескриптора ядру.

## Flutter-слой

### Модели

- `ProxyProfile` — нормализованный профиль: протокол, адрес, порт, UUID/пароль, transport,
  TLS/REALITY-параметры, путь, Host, ALPN. Исходная ссылка хранится в `rawLink`.
- `AppSettings` — routing mode, DNS, Mux, анти-DPI, sniffing, IPv6, блокировка рекламы,
  автоподключение.
- `ConnectionPhase` / `CoreStatus` / `CoreLog`.

### Импорт

`LinkParser` поддерживает:

- `vless://` (uuid, flow, encryption, transport, TLS/REALITY);
- `vmess://` (base64 JSON);
- `trojan://`;
- `ss://` (SIP002 и legacy base64; плагины не поддерживаются);
- `socks://` / `socks5://`;
- несколько ссылок в одном тексте;
- base64-подписку целиком;
- дедупликацию по `type|host|port|id|path`.

`SubscriptionService` скачивает URL через `dart:io HttpClient`, читает
`subscription-userinfo` (трафик/срок) и отдаёт тело парсеру. Данные хранятся только в
`SharedPreferences`.

Помимо base64-списков поддерживается JSON-подписка Happ/v2rayTun: массив объектов
`{"remarks": "...", "outbounds": [...], "routing": {...}, "dns": {...}}`. Такой
элемент сохраняется как `ProxyProfile.rawConfig`; при подключении `XrayConfigBuilder`
подставляет TUN inbound, retag-ит правила на `tun`, включает статистику и при
необходимости блокирует IPv6, сохраняя outbounds/DNS/routing панели.

### Сборка конфига

`XrayConfigBuilder.build(profile, settings)` создаёт:

- `inbounds`: один TUN inbound (`tag: tun`, MTU 1500, sniffing);
- `outbounds`:
  - `proxy` — выбранный протокол;
  - `direct` — freedom с `sockopt.domainStrategy = UseIP`;
  - `block` — blackhole;
  - `fragment` — freedom с `fragment` и `dialerProxy` на прокси (если анти-DPI включён);
- `routing.rules`:
  - локальные домены и приватные CIDR → direct;
  - рекламные домены → block (если включено);
  - `::/0` → block (если IPv6 выключен);
  - порт 53 → proxy (DNS-запросы приложений уходят через туннель);
- `dns`: DoH Cloudflare/Google/Quad9, `queryStrategy` UseIPv4/UseIP;
- `policy.system.statsOutboundUplink/Downlink` — для счётчиков трафика.

Проверка `REALITY`:

- разрешены только `tcp` (RAW), `grpc`, `xhttp`;
- `Reality + ws/http/httpupgrade` отклоняется до запуска ядра, потому что Xray 26.x
  возвращает `REALITY only supports RAW, XHTTP and gRPC`.

Конфиги проверялись бинарником Xray 26.11.9 (`xray -test`) для VLESS/VMess/Trojan/SS/SOCKS,
REALITY, WS, XHTTP, fragment, mux, DoH.

## Android

### Компоненты

- `MainActivity` — MethodChannel, запрос `VpnService.prepare()` и разрешения на
  уведомления, запуск foreground-сервиса.
- `TitaVpnService` — `VpnService`:
  - `Builder`: адрес `10.8.0.2/32`, маршрут `0.0.0.0/0`, DNS `1.1.1.1`/`8.8.8.8`,
    MTU 1500, `setBlocking(true)`, исключение собственного пакета
    (`addDisallowedApplication`), чтобы сокеты ядра не попали в туннель;
  - при включённом IPv6 добавляет `fd00::2/128` и маршрут `::/0`;
  - foreground-уведомление с кнопкой «Отключить»;
  - сохранение последнего конфига для восстановления после перезапуска (always-on VPN).
- `CoreManager` — синглтон:
  - копирует `geoip.dat`, `geosite.dat`, `geoip-only-cn-private.dat` из APK assets
    в `app_assets` (Xray проверяет их через `os.Stat`, а не через AssetManager);
  - `Libv2ray.initCoreEnv(filesDir/assets, deviceKey)`;
  - `Seq.setContext(context)`;
  - один worker-thread на старт/стоп;
  - `CoreController.startLoop(config, tunFd)`;
  - `queryAllOutboundTrafficStats()` → сумма uplink/downlink;
  - кольцевой буфер логов (300 строк);
  - защита от гонок через `generation`.

### Почему libXray без tun2socks

Новый `AndroidLibXrayLite` (v26.12.11) умеет принимать TUN fd напрямую:
`CoreController.startLoop(config, tunFd)` устанавливает `xray.tun.fd`, и Xray использует
встроенный gVisor-стек. Отдельный `hev-socks5-tunnel` не нужен — меньше слоёв, меньше
потребление батареи и меньше точек отказа.

### Разрешения

- `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_LOCAL_NETWORK`;
- `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_SPECIAL_USE`;
- `POST_NOTIFICATIONS`;
- сервис объявлен с `android:permission="android.permission.BIND_VPN_SERVICE"` и
  `foregroundServiceType="specialUse"`.

## iOS

### Компоненты

- `TitaVpnPlugin` (Runner target):
  - `NETunnelProviderManager.loadAllFromPreferences`;
  - создаёт/обновляет `NETunnelProviderProtocol` с `providerConfiguration`
    (`config`, `label`, `ipv6`, `sniffing`);
  - `saveToPreferences` → `startVPNTunnel()`;
  - статус, трафик и логи читает из App Group `UserDefaults`.
- `PacketTunnelProvider` (extension):
  - читает конфиг из `providerConfiguration`;
  - `NEPacketTunnelNetworkSettings`: IPv4 `10.8.0.2/32`, IPv6 `fd00:2::2/128`, default
    routes, исключения локальных сетей, DNS `1.1.1.1`/`8.8.8.8`, MTU 1400;
  - `MXray.XrayBridge` создаёт socketpair, устанавливает `tunMTU = 1400`, запускает
    Xray-core 26.11.9;
  - счётчики трафика и состояние пишутся в App Group;
  - `onPacketPathFailure` логируется.

### Почему MXray

- Готовый мост `NEPacketTunnelFlow ↔ Xray TUN` без tun2socks.
- В отличие от slim-сборок, включает VLESS, VMess, **Trojan, Shadowsocks**, REALITY,
  WS, gRPC, XHTTP.
- Настройки памяти под лимит Network Extension (~50 МБ), повтор записи при `ENOBUFS`.
- SwiftPM, iOS 15+, Xcode 16+.

### Ограничения iOS

- Нужен платный Apple Developer Account и entitlement Network Extensions.
- Packet Tunnel нельзя проверить в симуляторе.
- Расширение имеет жёсткий лимит памяти; тяжёлые geo-файлы не используются.
- Сборку и подпись можно выполнить только на macOS.

## Трафик и логи

- Android: `queryAllOutboundTrafficStats()` возвращает дельты, `CoreManager` суммирует.
  Flutter опрашивает статус раз в секунду и считает скорость по разнице.
- iOS: `XrayBridge.getAndClearStats()` суммирует байты в extension и пишет в App Group;
  Flutter читает их из `UserDefaults`.
- Логи: Android — callback `CoreEmitter` + кольцевой буфер; iOS — собственные сообщения
  extension (конфиг/секреты не логируются). Всё остаётся на устройстве.

## Desktop и Android TV

**Desktop (Windows/macOS/Linux).** Ядро — официальный бинарник `sing-box` или
`xray`, запущенный дочерним процессом (`lib/core/services/desktop_engine.dart`).
Оно поднимает mixed-инбаунд `127.0.0.1:2080` (SOCKS5 + HTTP). На Windows
`SystemProxy` пишет `ProxyEnable/ProxyServer` в HKCU и вызывает
`InternetSetOption`, поэтому браузеры подхватывают прокси без перезапуска. Для TUN
используется sing-box + `wintun.dll`, нужны права администратора. Файл-маркер
`%APPDATA%\TitaVpnCL\proxy.marker` позволяет убрать прокси после аварийного
завершения, не трогая чужой прокси.

**Android TV.** Тот же APK: `LEANBACK_LAUNCHER`, баннер 320×180,
`touchscreen required=false`. При ширине ≥ 900 dp включается боковая навигация;
кнопка-пингвин получает фокус и обрабатывает OK/Enter через
`FocusableActionDetector`. QR скрывается, если `PackageManager.FEATURE_LEANBACK`
сообщает о TV (камеры нет).

## Безопасность

- Конфиги и подписки не отправляются никуда, кроме запрошенного URL подписки.
- На Android `allowBackup=false`; iOS данные в песочнице + App Group.
- TLS-отпечаток маскируется под Chrome (`uTLS`), DNS шифруется DoH.
- При выключенном IPv6 весь IPv6-трафик блокируется правилом, а не утекает напрямую.
- APK в `dist/` подписан debug-ключом; для продакшена используйте свой keystore.

## Известные компромиссы

- Протоколы делятся по ядрам: Hysteria2/Hysteria/TUIC/WireGuard/AnyTLS требуют
  sing-box, JSON-профили Happ/v2rayTun — Xray. Приложение сообщает об этом до
  подключения.
- На Android/iOS смена ядра требует перезапуска (один Go-runtime на процесс);
  на desktop ядра живут в отдельных процессах и переключаются без перезапуска.
- Xray 26.11 считает `fragment` deprecated, но использует его; переход на `finalmask`
  сломает совместимость с Apple-сборкой, поэтому оставлен старый синтаксис.
- iOS-код нельзя скомпилировать на Windows; он проверен статически и по документации
  зависимостей, но требует финальной сборки в Xcode.
