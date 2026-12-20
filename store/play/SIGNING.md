# Release signing / Play upload key

## Файлы

- Keystore: `android/app/titavpncl-release.jks`
- Пароли: `android/key.properties` (не коммитить)
- Alias: `titavpncl`
- Тип: RSA 4096, SHA384withRSA
- Срок действия: до 06.05.2054
- Certificate DN: `CN=TitaVpnCL, OU=Mobile, O=TitaVpnCL, L=Moscow, ST=Moscow, C=RU`
- Certificate SHA-1: `46:B2:F9:73:4B:99:14:C9:A9:40:9A:10:81:38:21:A2:2D:5D:43:F3`
- Certificate SHA-256: `20:9D:08:10:54:0A:94:1A:CF:F1:D9:25:A0:42:F2:F5:C5:1E:3F:D8:B8:BC:E7:8B:40:77:EF:B0:8F:EA:6F:F5`

## Как собирать

```bash
flutter build appbundle --release
flutter build apk --release --split-per-abi
```

Gradle автоматически читает `android/key.properties` и подписывает release-сборки.
Если файла нет, используется debug-ключ (только для локальной разработки).

## Play App Signing

Рекомендуется включить Google Play App Signing. Этот keystore — **upload key**:
им подписывается AAB, а Google хранит отдельный app signing key и переподписывает
APK для пользователей.

## Резервная копия — критично

Скопируйте **оба** файла в два независимых безопасных места (менеджер паролей +
офлайн-носитель):

- `android/app/titavpncl-release.jks`
- `android/key.properties`

Не отправляйте их в git, чат, облако с публичным доступом или в Play Console.
В `.gitignore` уже исключены `*.jks`, `*.keystore`, `/android/key.properties`.

При потере upload key можно запросить reset в Play Console, но это задержит
обновления. При потере app signing key (если Google Play App Signing выключен)
обновить приложение будет невозможно.

## Проверка

```bash
apksigner verify --print-certs dist-play/TitaVpnCL-1.0.7-play-arm64-v8a.apk
jarsigner -verify dist-play/TitaVpnCL-1.0.7-play.aab
bundletool validate --bundle dist-play/TitaVpnCL-1.0.7-play.aab
```

Ожидаемый signer: `CN=TitaVpnCL`, не `CN=Android Debug`.

