# TitaVpnCL 1.0.7 — релиз

VPN-клиент на Xray-core и sing-box для Android, Android TV и Windows.

## Файлы

| Файл | Назначение |
|---|---|
| TitaVpnCL-Setup.exe | Установщик Windows 10/11 x64 (рекомендуется) |
| TitaVpnCL-1.0.7-windows-x64.zip | Портативная Windows-версия |
| TitaVpnCL-1.0.7-arm64-v8a.apk | Android, современные телефоны |
| TitaVpnCL-1.0.7-armeabi-v7a.apk | Android, старые 32-битные устройства |
| TitaVpnCL-1.0.7-universal.apk | Android, все архитектуры |
| TitaVpnCL-1.0.7-tv-arm64-v8a.apk | Android TV, современные приставки |
| TitaVpnCL-1.0.7-tv-armeabi-v7a.apk | Android TV, старые приставки |
| TitaVpnCL-1.0.7-play.aab | Google Play (загрузка в Play Console) |

SHA-256 всех файлов — в `SHA256SUMS.txt`.

## Что нового в 1.0.7

- Исправлен health-check Xray: проверяется SOCKS 10808, а не несуществующий 2080.
- Добавлена реальная проверка трафика через локальный прокси: видна ошибка
  gRPC/сервера, а не ложное «прокси не отвечает».
- Health-check срабатывает после 3 неудач подряд (таймаут 1.5 с).
- Проверка прав администратора до запуска TUN с понятным сообщением.
- Полный лог ядра в `%APPDATA%\TitaVpnCL\engine.log` и копирование логов.
- Windows-установщик с тёмным дизайном и иконкой пингвина.
- Android TV: leanback-запуск, баннер, боковое меню и D-pad.

## Установка

### Windows

Запустите `TitaVpnCL-Setup.exe`. Установка per-user, без UAC.
SmartScreen может предупредить (нет code-signing сертификата):
«Подробнее» → «Выполнить всё равно».

Портативная версия: распакуйте zip и запустите `TitaVpnCL.exe`.

### Android

Установите APK. Для arm64-телефонов — `TitaVpnCL-1.0.7-arm64-v8a.apk`.
Разрешите установку из неизвестных источников.

### Android TV

`adb connect <ip>:5555` → `adb install -r TitaVpnCL-1.0.7-tv-arm64-v8a.apk`
или используйте Downloader / USB-флешку.

### Google Play

AAB предназначен для загрузки в Play Console. Публикация требует аккаунта
разработчика Google Play ($25), проверки личности и 2FA.

## Подписи

- APK в этом релизе (кроме play.aab) подписаны **debug-ключом** и обновляют
  предыдущие debug-сборки.
- `TitaVpnCL-1.0.7-play.aab` подписан **release-ключом** `TitaVpnCL`.
- Не устанавливайте release-APK поверх debug-версии без удаления старого
  приложения.

## Проверка

```powershell
Get-FileHash .\TitaVpnCL-Setup.exe -Algorithm SHA256
```

Сверьте с `SHA256SUMS.txt`.

## Приватность

Без рекламы, аналитики и собственного сервера. Конфиги хранятся только на
устройстве. VPN-трафик идёт напрямую на выбранный вами сервер.
