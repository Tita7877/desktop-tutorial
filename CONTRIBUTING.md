# Участие в разработке TitaVpnCL

Спасибо за интерес к проекту. Ниже — как собрать, протестировать и прислать
изменения.

## Перед началом

- Прочитайте [README.md](README.md) и [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
- Для больших изменений сначала создайте issue с описанием идеи.
- Не присылайте приватные ключи, UUID, пароли и рабочие подписки в issue/PR.

## Требования

| Компонент | Версия |
|---|---|
| Flutter | 3.50.3+ |
| Dart | 3.14+ |
| JDK | 17 |
| Android SDK | 36 |
| Visual Studio | 2022 + Desktop C++ (для Windows) |
| Inno Setup | 7 (для setup.exe) |

## Сборка

```bash
flutter pub get
flutter analyze
flutter test
```

Android:

```bash
powershell -ExecutionPolicy Bypass -File tool/fetch_android_libs.ps1
flutter build apk --release --split-per-abi
```

Windows:

```powershell
powershell -ExecutionPolicy Bypass -File tool/fetch_desktop_engines.ps1
flutter build windows --release
```

Установщик:

```powershell
powershell -ExecutionPolicy Bypass -File tool/build_installer.ps1
```

## Стиль кода

- `dart format` для Dart, `flutter analyze` без ошибок.
- Не добавляйте `print` в UI-поток; используйте `CoreLog`/`engine.log`.
- Новые протоколы и транспорты — с тестами в `test/`.
- Конфиги Xray/sing-box не должны содержать абсолютных путей устройства.
- Секреты и `key.properties` не коммитятся.

## Pull request

1. Форк → ветка `feature/...` или `fix/...`.
2. Один PR — одна логическая правка.
3. Опишите платформу, ядро и шаги проверки.
4. Приложите логи без приватных данных.
5. Убедитесь, что `flutter test` проходит.

## Лицензия

Отправляя PR, вы соглашаетесь, что ваш вклад распространяется по
**GNU GPL v3.0**, как и остальной проект.
