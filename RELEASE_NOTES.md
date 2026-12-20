![TitaVpnCL — VPN-клиент для Android, Android TV и Windows](https://raw.githubusercontent.com/Tita7877/desktop-tutorial/main/assets/branding/github-banner.png)

# TitaVpnCL 1.0.7 — релиз

VPN-клиент на Xray-core и sing-box для Android, Android TV и Windows.
Без рекламы, аналитики и собственного сервера.

## Скачать

| Платформа | Файл | Размер |
|---|---|---|
| **Windows 10/11 x64** | [TitaVpnCL-Setup.exe](https://github.com/Tita7877/desktop-tutorial/releases/download/v1.0.7/TitaVpnCL-Setup.exe) | 40,5 МБ |
| **Windows portable** | [TitaVpnCL-1.0.7-windows-x64.zip](https://github.com/Tita7877/desktop-tutorial/releases/download/v1.0.7/TitaVpnCL-1.0.7-windows-x64.zip) | 57,8 МБ |
| **Android arm64** | [TitaVpnCL-1.0.7-arm64-v8a.apk](https://github.com/Tita7877/desktop-tutorial/releases/download/v1.0.7/TitaVpnCL-1.0.7-arm64-v8a.apk) | 129,7 МБ |
| **Android armeabi-v7a** | [TitaVpnCL-1.0.7-armeabi-v7a.apk](https://github.com/Tita7877/desktop-tutorial/releases/download/v1.0.7/TitaVpnCL-1.0.7-armeabi-v7a.apk) | 121,3 МБ |
| **Android universal** | [TitaVpnCL-1.0.7-universal.apk](https://github.com/Tita7877/desktop-tutorial/releases/download/v1.0.7/TitaVpnCL-1.0.7-universal.apk) | 359,4 МБ |
| **Android TV arm64** | [TitaVpnCL-1.0.7-tv-arm64-v8a.apk](https://github.com/Tita7877/desktop-tutorial/releases/download/v1.0.7/TitaVpnCL-1.0.7-tv-arm64-v8a.apk) | 129,7 МБ |
| **Android TV armeabi-v7a** | [TitaVpnCL-1.0.7-tv-armeabi-v7a.apk](https://github.com/Tita7877/desktop-tutorial/releases/download/v1.0.7/TitaVpnCL-1.0.7-tv-armeabi-v7a.apk) | 121,3 МБ |
| **Google Play** | [TitaVpnCL-1.0.7-play.aab](https://github.com/Tita7877/desktop-tutorial/releases/download/v1.0.7/TitaVpnCL-1.0.7-play.aab) | 236,1 МБ |

SHA-256 всех файлов — в [SHA256SUMS.txt](https://github.com/Tita7877/desktop-tutorial/releases/download/v1.0.7/SHA256SUMS.txt).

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

---

⭐ Если TitaVpnCL полезен — поставьте звезду репозиторию. Это помогает проекту.
