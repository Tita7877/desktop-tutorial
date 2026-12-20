# TitaVpnCL для компьютера (Windows / macOS / Linux)

Desktop-версия — тот же Flutter-интерфейс, что и на телефоне. Отличие только в
транспорте: на Android/iOS ядро работает внутри `VpnService` / Network Extension, а
на ПК официальные бинарники `sing-box` / `xray` запускаются дочерним процессом и
поднимают локальный SOCKS5/HTTP-прокси.

```
TitaVpnCL (Flutter)
        │
        ├── sing-box run -c tita-singbox.json   → 127.0.0.1:2080 (SOCKS5 + HTTP)
        │                                          + системный прокси Windows
        └── xray run -c tita-xray.json          → 127.0.0.1:10808 / 10809
```

## Готовые сборки

- `dist/TitaVpnCL-Setup.exe` — установщик Windows x64 (рекомендуется).
- `dist/TitaVpnCL-1.0.7-windows-x64.zip` — портативная версия.

Установщик ставит приложение в `%LOCALAPPDATA%\Programs\TitaVpnCL` без UAC,
создаёт ярлыки и запись в «Программах и компонентах». Подробности:
[`installer/README.md`](../installer/README.md).

SmartScreen может предупредить, потому что exe не подписан платным сертификатом:
«Подробнее» → «Выполнить всё равно».

## Режимы

| Режим | Как работает | Права |
|---|---|---|
| Системный прокси (по умолчанию) | `ProxyEnable/ProxyServer` в HKCU + `InternetSetOption`; браузеры и большинство приложений идут через `127.0.0.1:2080` | обычные |
| TUN (только sing-box) | Виртуальный адаптер, весь трафик ОС | администратор / root |
| Ручной прокси | Укажите SOCKS5/HTTP `127.0.0.1:2080` в приложении | обычные |

Системный прокси отключается при отключении VPN и при закрытии приложения.
macOS/Linux не имеют единого переключателя системного прокси — используйте
`127.0.0.1:2080` вручную или настройки сети.

## Сборка Windows

### Обычный путь

1. Установите **Visual Studio 2022** с workload «Desktop development with C++»
   (MSVC, Windows SDK, CMake) и **JDK 17**.
2. Включите **Developer Mode** (Параметры → Для разработчиков). Он нужен Flutter,
   чтобы создавать symlink'и плагинов.
3. Скачайте ядра:

   ```powershell
   powershell -ExecutionPolicy Bypass -File tool/fetch_desktop_engines.ps1
   ```

4. Соберите:

   ```powershell
   flutter pub get
   flutter build windows --release
   Copy-Item desktop\engine\windows\* build\windows\x64\runner\Release\engine\ -Recurse
   ```

5. Готово: `build\windows\x64\runner\Release\TitaVpnCL.exe`. Для переноса
   скопируйте всю папку `Release` (рядом должны быть `data`, `engine`,
   `flutter_windows.dll`).

### Без Visual Studio и без прав администратора

Можно собрать портативным MSVC (как была собрана эта версия):

1. Скачайте MSVC + Windows SDK скриптом
   [`portable-msvc.py`](https://gist.github.com/mmozeiko/7f3162ec2988e81e56d5c4e22cde9977):

   ```powershell
   python portable-msvc.py --vs 2022 --accept-license --target x64
   ```

2. Скачайте портативные CMake и Ninja, положите `ninja.exe` в `PATH`.
3. Flutter не видит такую установку, поэтому:
   - создайте junction
     `windows\flutter\ephemeral\.plugin_symlinks\jni` → пакет `jni` из pub-cache;
   - положите `flutter_windows.dll`, `.lib`, `icudtl.dat` и `cpp_client_wrapper`
     из `bin\cache\artifacts\engine\windows-x64` в
     `windows\flutter\ephemeral\`;
   - сгенерируйте `generated_config.cmake` командой
     `flutter build windows --config-only` (она завершится ошибкой symlink, но файл
     создаст) или вручную;
   - для build hooks положите `vswhere.exe`, который печатает JSON с
     `installationPath` вашего портативного MSVC, в
     `%PROGRAMFILES(X86)%\Microsoft Visual Studio\Installer`;
   - соберите CMake с генератором **Ninja** внутри окружения `setup_x64.bat`.

Это обходной путь для машин без администратора. Для обычной разработки
используйте Visual Studio.

### Установщик

1. Убедитесь, что собрана папка `dist/TitaVpnCL-1.0.7-windows-x64`.
2. Установите **Inno Setup 7** (в проекте используется
   `C:\Program Files\Inno Setup 7\ISCC.exe`).
3. Соберите:

   ```powershell
   powershell -ExecutionPolicy Bypass -File tool/build_installer.ps1
   ```

   Результат: `dist/TitaVpnCL-Setup.exe`.

Сценарий и оформление: [`installer/TitaVpnCL.iss`](../installer/TitaVpnCL.iss),
[`installer/README.md`](../installer/README.md).

## Сборка macOS

1. macOS 13+, Xcode 15+, CocoaPods.
2. `bash tool/fetch_desktop_engines.sh` — скачает `sing-box` и `xray` в
   `desktop/engine/macos`.
3. `flutter build macos --release`.
4. Скопируйте `desktop/engine/macos/*` в
   `build/macos/Build/Products/Release/TitaVpnCL.app/Contents/MacOS/engine/`.
5. Подпишите приложение своим сертификатом (`codesign --deep --force -s "..."`).
   Без подписи Gatekeeper не запустит сборку на другом Mac.

TUN на macOS требует запуска от root (`sudo`); по умолчанию используйте локальный
прокси.

## Сборка Linux

1. `sudo apt install libgtk-3-dev ninja-build clang cmake pkg-config`
2. `bash tool/fetch_desktop_engines.sh`
3. `flutter build linux --release`
4. Скопируйте `desktop/engine/linux/*` в
   `build/linux/x64/release/bundle/engine/`.
5. Запускайте `build/linux/x64/release/bundle/titavpncl`.

TUN на Linux требует `CAP_NET_ADMIN`/root.

## Где хранятся данные

| ОС | Путь |
|---|---|
| Windows | `%APPDATA%\com.titavpncl\titavpncl\shared_preferences.json` |
| macOS | `~/Library/Preferences/com.titavpncl.titavpncl.plist` |
| Linux | `~/.local/share/com.titavpncl.titavpncl/shared_preferences.json` |

Рабочие конфиги ядра: `%APPDATA%\TitaVpnCL\tita-singbox.json` и
`tita-xray.json` (Windows), `~/Library/Application Support/TitaVpnCL` (macOS),
`~/.config/titavpncl` (Linux).

## Диагностика

| Симптом | Что проверить |
|---|---|
| «Ядра sing-box/xray не найдены» | рядом с exe должна быть папка `engine` с `sing-box.exe`/`xray.exe`; либо задайте `TITAVPN_ENGINE_DIR` |
| Прокси не работает в браузере | включён ли «Системный прокси»; проверьте `127.0.0.1:2080` вручную |
| TUN не запускается | запустите от администратора; TUN доступен только для sing-box |
| Порт занят | приложение само выбирает свободный порт 2080–2083 и показывает его в настройках |
| Антивирус ругается | сборка не подписана; добавьте папку в исключения или соберите сами |
| Системный прокси остался включённым | отключите VPN в приложении; при аварийном завершении — Параметры Windows → Сеть → Прокси |
