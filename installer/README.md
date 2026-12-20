# TitaVpnCL — установщик Windows

`dist/TitaVpnCL-Setup.exe` — обычный мастер установки на **Inno Setup 7**.

## Что делает установщик

- Ставит приложение **для текущего пользователя** в
  `%LOCALAPPDATA%\Programs\TitaVpnCL` — без UAC и прав администратора.
- Копирует приложение целиком: `TitaVpnCL.exe`, `data`, `engine` (sing-box + Xray),
  `README.txt`, `fix-blocked-files.bat`.
- Создаёт ярлык в меню «Пуск»; ярлык на рабочем столе — по желанию (галочка).
- Добавляет запись «TitaVpnCL 1.0.7» в «Программы и компоненты» с иконкой пингвина.
- По завершении может сразу запустить приложение.
- При удалении предлагает удалить профили, подписки и настройки (по умолчанию
  данные сохраняются).

## Дизайн

- Нативный тёмный стиль Inno Setup 7: `WizardStyle=modern dark polar includetitlebar`.
- Слева — фирменная панель с пингвином, кольцами и надписью `TitaVpnCL`.
- В заголовке внутренних страниц — круглый значок пингвина.
- Иконка `setup.exe`, приложения, ярлыков и деинсталлятора — пингвин.
- Русский язык, кастомные тексты приветствия и финиша.

## Сборка

1. Соберите Windows-версию приложения (см. `docs/DESKTOP_BUILD.md`) так, чтобы
   существовала папка `dist/TitaVpnCL-1.0.7-windows-x64`.
2. Установите **Inno Setup 7** (или поправьте путь в скрипте).
3. Выполните:

   ```powershell
   powershell -ExecutionPolicy Bypass -File tool/build_installer.ps1
   ```

   или напрямую:

   ```powershell
   & "C:\Program Files\Inno Setup 7\ISCC.exe" installer\TitaVpnCL.iss
   ```

Результат: `dist/TitaVpnCL-Setup.exe`.

## Тихая установка

```powershell
TitaVpnCL-Setup.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART
```

Удаление:

```powershell
& "$env:LOCALAPPDATA\Programs\TitaVpnCL\unins000.exe" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART
```

## Файлы

| Файл | Назначение |
|---|---|
| `TitaVpnCL.iss` | сценарий Inno Setup |
| `assets/penguin.ico` | иконка установщика/приложения |
| `assets/wizard-*.bmp` | левая панель для 100–200% DPI |
| `assets/small-*.bmp` | значок в заголовке страниц |

## Подпись

Установщик не подписан сертификатом Microsoft, поэтому SmartScreen может
показать предупреждение: «Подробнее» → «Выполнить всё равно». Для продакшена
нужен code-signing сертификат (не тот же, что upload key Google Play).
