# TitaVpnCL — публикация в Google Play

## Важно

Я подготовил **release-keystore, подписанный AAB, APK, иконку, feature graphic,
скриншоты и тексты**, но **не могу сам создать аккаунт и нажать «Publish»**:

- Google Play Developer аккаунт стоит **$25** и требует подтверждения личности;
- вход защищён паролем и 2FA — передавать их нельзя;
- решения о публикации, тестировании и принятии политик принимает владелец аккаунта;
- VPN-приложения проходят дополнительную проверку.

Всё, что можно сделать локально, уже сделано. Ниже — точный порядок действий.

## 1. Что уже готово

| Файл | Назначение |
|---|---|
| `dist-play/TitaVpnCL-1.0.7-play.aab` | **главный файл для загрузки в Play Console** |
| `dist-play/TitaVpnCL-1.0.7-play-arm64-v8a.apk` | release-подписанный APK для прямой установки |
| `dist-play/TitaVpnCL-1.0.7-play-armeabi-v7a.apk` | для старых 32-битных устройств |
| `store/play/icon-512.png` | иконка магазина |
| `store/play/feature-graphic-1024x500.png` | feature graphic |
| `store/play/screenshots/*.png` | 5 скриншотов 1080×1920 (9:16) |
| `store/play/listing-ru.md` | название, описания, release notes |
| `store/play/privacy-policy.html` | политика конфиденциальности для публикации |
| `android/app/titavpncl-release.jks` | **upload key** (не потерять!) |
| `android/key.properties` | пароли к ключу (не публиковать) |

Проверка AAB: `bundletool validate` — OK, `versionCode=8`, `versionName=1.0.7`.
Тот же AAB ставится на телефоны и Android TV (leanback-манифест внутри).
Проверка подписи APK: `apksigner verify` — OK, сертификат `CN=TitaVpnCL`.

## 2. Создайте аккаунт разработчика

1. Откройте <https://play.google.com/console>.
2. Войдите в Google-аккаунт, который будет владельцем приложения.
3. Оплатите регистрационный взнос **$25**.
4. Заполните профиль разработчика (имя, адрес, email, телефон).
5. Пройдите проверку личности. Обычно занимает от нескольких часов до нескольких дней.
6. Включите 2FA, если ещё не включена.

## 3. Создайте приложение

1. Play Console → **Create app**.
2. App name: `TitaVpnCL — Xray VPN`.
3. Default language: **Russian (ru-RU)**.
4. App or game: **App**.
5. Free or paid: **Free**.
6. Примите declarations.
7. Package name: `com.titavpncl.app` (уже зашит в AAB; изменить после загрузки нельзя).

## 4. Настройте подпись

При первой загрузке AAB Play Console предложит **Play App Signing**. Выберите
**Use Google Play App Signing** (рекомендуется) и загрузите AAB, подписанный нашим
upload key.

- Upload key: `android/app/titavpncl-release.jks`
- Alias: `titavpncl`
- Пароль: в `android/key.properties`
- SHA-256 сертификата:
  `20:9D:08:10:54:0A:94:1A:CF:F1:D9:25:A0:42:F2:F5:C5:1E:3F:D8:B8:BC:E7:8B:40:77:EF:B0:8F:EA:6F:F5`

**Сделайте резервную копию keystore и key.properties в двух безопасных местах.**
Не коммитьте их и не отправляйте никому. При потере upload key можно запросить сброс,
но это задержит обновления.

## 5. Загрузите первый AAB

1. Play Console → **Testing → Internal testing**.
2. **Create new release**.
3. Upload `dist-play/TitaVpnCL-1.0.7-play.aab`.
4. Release name: `1.0.7`.
5. Release notes возьмите из `listing-ru.md`.
6. Сохраните и проверьте ошибки.
7. Добавьте себя (и тестировщиков) в список testers.
8. Отправьте на проверку внутреннего теста.
9. Установите приложение по ссылке internal testing и проверьте VPN на реальном
   сервере.

Для VPN-приложения желательно сначала пройти **internal testing**, затем **closed
testing**, и только потом **production**.

## 6. Заполните Store listing

Используйте `listing-ru.md`:

- название, краткое и полное описание;
- иконка 512×512;
- feature graphic 1024×500;
- 4 скриншота 1080×1920;
- категория **Tools**;
- контактный email (реальный);
- URL политики конфиденциальности.

### Политика конфиденциальности

Play требует **публичный URL**. Быстрый вариант — GitHub Pages:

1. Создайте публичный репозиторий, например `titavpncl-privacy`.
2. Положите `privacy-policy.html` как `index.html` и `icon-512.png` рядом.
3. Repository → Settings → Pages → Deploy from branch → `main` / root.
4. Получите URL вида
   `https://USERNAME.github.io/titavpncl-privacy/`.
5. Вставьте его в Play Console → App content → Privacy policy.
6. Замените в HTML все `TODO` (имя разработчика и email).

Можно использовать Google Sites, Notion public page или свой домен — главное,
чтобы URL открывался без авторизации.

## 7. App content — обязательные разделы

| Раздел | Что указать |
|---|---|
| Privacy policy | URL страницы выше |
| Ads | **No ads** |
| App access | Всё доступно без логина. Для проверки VPN добавьте тестовую ссылку/конфиг в инструкции для ревьюера |
| Content rating | Пройдите опрос честно; для VPN-утилиты обычно Everyone/Teen |
| Target audience | **18+** (или 13+, если готовы к Family policy); не выбирайте детей |
| Data safety | **No data collected / No data shared**; данные хранятся локально |
| VPN service | **Yes** — приложение использует VpnService для основного туннеля; нет рекламы, аналитики и скрытых функций |
| Government apps | No |
| Financial features | No |
| Health | No |
| News | No |

### App access / тестовая конфигурация

Google-ревьюер не сможет проверить VPN без сервера. В Play Console → App access
добавьте **отдельный тестовый VLESS/VMess-конфиг** с временным UUID и инструкцией:

```
1. На главной нажмите «+» в правом верхнем углу.
2. Выберите «Ввести вручную» (или «Вставить из буфера») и вставьте тестовую ссылку: <TEST_LINK>
3. Нажмите «Импортировать».
4. На главной нажмите на пингвина и разрешите VPN.
```

Не публикуйте тестовый конфиг в описании приложения и не коммитьте его в git —
он нужен только в закрытом поле Play Console.

### VPN и foreground service

- Приложение использует `VpnService` и `BIND_VPN_SERVICE` — это основная функция.
- Foreground service type: `specialUse`, subtype `vpn_tunnel`.
- Приложение не собирает трафик, не показывает рекламу и не перенаправляет трафик
  третьим лицам.
- `ACCESS_LOCAL_NETWORK` используется только для прямого доступа к локальной сети.
- `POST_NOTIFICATIONS` — уведомление о состоянии VPN.
- `usesCleartextTraffic=true` нужен для пользовательских HTTP-подписок; Play может
  показать предупреждение. Для строгой проверки можно позже добавить настройку
  «только HTTPS».

## 8. Проверка и публикация

1. Дождитесь проверки internal testing.
2. Установите сборку из Play на телефон, проверьте:
   - импорт ссылки;
   - импорт подписки;
   - подключение/отключение;
   - уведомление;
   - обновление подписки и пинги.
3. Создайте **Closed testing** (если нужна более широкая проверка).
4. Создайте **Production** release, выберите countries, подтвердите declarations.
5. Отправьте на review. VPN-приложения могут проверяться дольше обычных (до
   нескольких недель).

## 9. Будущие обновления

1. Измените `version` в `pubspec.yaml`, например `1.0.7+8`.
2. Соберите новый AAB:

```bash
flutter build appbundle --release
```

3. Загрузите `build/app/outputs/bundle/release/app-release.aab` в новый release.
4. Не меняйте package name и подпись.

## 10. Если Play отклоняет приложение

Типичные причины для VPN-клиента:

- нет публичной политики конфиденциальности;
- не заполнено declaration VPN service;
- ревьюер не может проверить основной функционал (нет тестового конфига);
- в описании обещан обход всех блокировок/анонимность;
- используется `usesCleartextTraffic` без объяснения;
- приложение выглядит как инструмент для нарушения правил площадки.

Исправьте конкретный пункт и отправьте новую версию. Не удаляйте приложение и не
создавайте дубликаты.

## 11. Что я не могу сделать за вас

- создать и оплатить Google Play Developer аккаунт;
- пройти проверку личности и 2FA;
- принять юридические соглашения от вашего имени;
- загрузить AAB в ваш аккаунт без доступа;
- гарантировать решение Google Review.

Всё остальное — файлы, подпись, тексты и инструкции — готово.

