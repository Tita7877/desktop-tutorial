# Сторонние компоненты

TitaVpnCL использует следующие open-source компоненты. Полные тексты лицензий находятся
в репозиториях по ссылкам.

| Компонент | Версия | Лицензия | Использование |
|---|---|---|---|
| [Flutter](https://flutter.dev) | 3.50.3 | BSD-3-Clause | UI-фреймворк |
| [Xray-core](https://github.com/XTLS/Xray-core) | 26.12.11 (Android), 26.11.9 (iOS) | MPL-2.0 | Ядро прокси/VPN |
| [AndroidLibXrayLite](https://github.com/2dust/AndroidLibXrayLite) | v26.12.11 | LGPL-3.0 | Android AAR `libv2ray` |
| [libXray](https://github.com/XTLS/libXray) | 26.11.9 | MIT | Обёртка Xray-core для Apple |
| [MXray](https://github.com/themoein100/MXray) | 1.1.8 | Apache-2.0 | NetworkExtension-мост и Apple-сборка Xray |
| [Rubik](https://github.com/google/fonts/tree/main/ofl/rubik) | variable | SIL OFL 1.1 | Шрифт интерфейса |
| [shared_preferences](https://pub.dev/packages/shared_preferences) | 2.5.x | BSD-3-Clause | Локальное хранилище |
| [AndroidX Core](https://developer.android.com/jetpack/androidx) | 1.13.1 | Apache-2.0 | Уведомления, ServiceCompat |
| [cupertino_icons](https://pub.dev/packages/cupertino_icons) | 1.0.8 | MIT | Иконки |

MXray включает:
- `LibXray.xcframework`, собранный из XTLS/libXray (MIT) и Xray-core (MPL-2.0);
- Swift-обёртку, частично производную от SwiftyXrayKit (Apache-2.0).

`AndroidLibXrayLite` распространяется по LGPL-3.0. Исходный код библиотеки доступен по
ссылке выше; TitaVpnCL распространяется по GPL-3.0, что совместимо с LGPL-3.0 и позволяет
пересобрать/заменить библиотеку.

Шрифт Rubik распространяется по SIL Open Font License 1.1; текст лицензии —
[`assets/fonts/OFL.txt`](assets/fonts/OFL.txt).

Иконка и анимация пингвина созданы специально для TitaVpnCL и распространяются вместе с
кодом проекта по GPL-3.0.
